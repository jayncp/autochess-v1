extends RefCounted
## 调试工具的页面的冒烟检查（docs/plans/debug-tools.md 第 8 节），由 run_tests.gd 的冒烟流程调用：
## 调试控制台：选的面板（拿一张牌：默认是角色、按星级筛、觉醒版；给一条天赋：按品质筛、拿了的灰着；指定下一次天赋）；
## 代打这一回合、代打到第 N 回合（默认是后面第一个天赋或事件的回合；重新载入备战页面，天赋没选时自动打开选天赋的弹窗）；
## 赢这一回合（进下一回合、卡包进手牌）、输这一回合（扣生命）、有天赋没选时灰着、输到出局进结算页；
## 对局记录的一局的页面：调试的赢、输的回合有调试的标记、没有"看战斗"；开发模式开着时每个回合有"从这里开始"、没打完的记录最后一个回合
## 有"接着打"（关着时都没有）；从这里开始进备战页面、有正在打的一局时先确认；接着打回到记录停下的那一刻；接不了的暗着、点了说原因；
## 对局记录的列表：用过调试的有调试的标记，接出来的有"接自 xx 第 N 回合"，构造出来的写脚本的名字、能接着打。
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
	await _check_choosers()
	await _check_bot()
	await _check_win_lose()
	await _check_play_from()
	await _check_built()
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


## 拿一张牌：默认是角色、全部星级；搜索框按卡名找，不管筛选（筛着 3★ 的角色也找得到别的星级的装备），清空回到筛选；
## 筛 3★、打开觉醒版，点第一张拿到的是它的觉醒版；给一条天赋：筛金色，按编号搜找得到银色的，清空回到筛选；点第一条拿到（额外的天赋），
## 再打开时它灰着；指定下一次天赋：有搜索框，点了记下、提示一句
func _check_choosers() -> void:
	await _open_run(72)
	var state := run.player
	var cards: ItemChooser = page.open_console().open_cards()
	await runner._frames(1)
	var kinds := cards.shown().map(func(b): return b.get_meta("entry").tags.kind)
	if kinds.size() != CardDB.ids("character").size() or kinds.any(func(k): return k != "character"):
		_fail("拿一张牌：默认是全部的角色，实际 %d 张" % kinds.size())
	cards.set_filter("star", 3)
	var equip: String = CardDB.ids("equipment").filter(func(e): return CardDB.card(e).star != 3)[0]
	var search: LineEdit = cards.find_child("Search", true, false)
	search.text = CardDB.card_name(equip)
	search.text_changed.emit(search.text)
	var found := cards.shown().map(func(b): return String(b.name))
	if not equip in found or found.any(func(e): return not CardDB.card_name(e).contains(CardDB.card_name(equip))):
		_fail("搜索“%s”：不管筛选、按卡名找到它，实际 %s" % [CardDB.card_name(equip), found])
	search.text = ""
	search.text_changed.emit("")
	if cards.shown().any(func(b): return b.get_meta("entry").tags.kind != "character" or b.get_meta("entry").tags.star != 3):
		_fail("清空搜索：回到筛选（3★ 的角色）")
	cards.set_toggled(true)
	var first: UiButton = cards.shown()[0]
	var entry: Dictionary = first.get_meta("entry")
	if entry.tags.star != 3 or not first.text.contains(CardDB.AWAKENED_MARK):
		_fail("筛 3★、打开觉醒版：按钮上是觉醒版的名字，实际 %s" % first.text)
	first.pressed.emit()
	await runner._frames(2)
	if state.hand[-1].card != CardDB.awakened_id(entry.id) or page.find_children("*", "ItemChooser", true, false).any(func(c): return not c.is_queued_for_deletion()):
		_fail("点了拿到觉醒版、面板关掉，实际手牌最后一张 %s" % state.hand[-1].card)
	var talents: ItemChooser = page.open_console().open_talents()
	await runner._frames(1)
	talents.set_filter("quality", 2)
	var gold: Array = talents.shown().filter(func(b): return not b.disabled)
	if gold.is_empty() or talents.shown().any(func(b): return b.get_meta("entry").tags.quality != 2):
		_fail("给一条天赋：筛金色只有金色的")
		return
	var silver: String = TalentDB.solo().keys().filter(func(t): return int(TalentDB.talent(t).quality) == 1)[0]
	talents.set_search(silver.to_upper())
	if not talents.shown().any(func(b): return b.name == silver) or talents.shown().any(func(b): return not b.text.containsn(silver)):
		_fail("给一条天赋：按编号搜 %s（不分大小写）找得到它，不管筛选" % silver)
	talents.set_search("")
	if talents.shown().any(func(b): return b.get_meta("entry").tags.quality != 2):
		_fail("给一条天赋：清空搜索回到筛选（金色）")
	var id: String = gold[0].name
	gold[0].pressed.emit()
	await runner._frames(2)
	if run.extra_talents().map(func(e): return e.id) != [id]:
		_fail("点了拿到这条天赋（额外的），实际 %s" % [run.extra_talents()])
	talents = page.open_console().open_talents()
	await runner._frames(1)
	if not talents.find_child(id, true, false).disabled:
		_fail("拿了的天赋再打开时灰着")
	talents.close()
	var next: ItemChooser = page.open_console().open_next_talent()
	await runner._frames(1)
	if next.find_child("Search", true, false) == null:
		_fail("指定下一次天赋：有搜索框")
	var forced: UiButton = next.shown().filter(func(b): return not b.disabled)[0]
	var forced_id := String(forced.name)
	forced.pressed.emit()
	await runner._frames(1)
	if state.next_talent != forced_id or not page.find_children("*", "Label", true, false).any(func(l): return l.text == tr("ui.debug.next_talent_set") % forced_id):
		_fail("指定下一次天赋：记下、提示一句")
	AdventureRun.current = null
	RunSave.clear()


## 代打这一回合：进第 2 回合、重新载入了页面；代打到第 N 回合：默认第 3 回合（选天赋），加减号改；停在第 3 回合开始、选天赋的弹窗自动打开
func _check_bot() -> void:
	await _open_run(73)
	if not await _press("BotRound") or run.player.turn != 2 or manager.current_scene == page or not manager.current_scene.has_method("apply"):
		_fail("代打这一回合：应进第 2 回合、重新载入备战页面，实际第 %d 回合" % run.player.turn)
	page = manager.current_scene
	var console: DebugConsole = page.open_console()
	await runner._frames(1)
	var to: UiButton = console.find_child("BotTo", true, false)
	if console.target != 3 or to.text != tr("ui.debug.bot_to") % 3 or not console.find_child("Less", true, false).disabled:
		_fail("代打到第 N 回合：默认是第 3 回合（选天赋），减号灰着，实际 %d" % console.target)
	console.find_child("More", true, false).pressed.emit()
	console.find_child("Less", true, false).pressed.emit()
	to.pressed.emit()
	await runner._frames(4)
	page = manager.current_scene
	if run.player.turn != 3 or not run.player.talent_offer() or page.find_children("*", "TalentLayer", true, false).is_empty():
		_fail("代打到第 3 回合：停在回合开始、选天赋的弹窗自动打开，实际第 %d 回合" % run.player.turn)
	AdventureRun.current = null
	RunSave.clear()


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


## 一局的页面上的"从这里开始""接着打"，列表里的标记
func _check_play_from() -> void:
	AdventureRun.current = null
	RunSave.clear()
	# 打到第 4 回合，加点金币、运营、选了对手，放弃
	run = AdventureRun.start(74)
	var bot := RunBot.new(run.player)
	while run.player.turn < 4:
		bot.play_round(run)
	run.player.debug_gold(9)
	bot.play(run)
	var stopped := RunRecord._norm(run.to_dict())
	RunRecord.abandon()
	AdventureRun.current = null
	RunSave.clear()
	var path := RunRecord.dir.path_join(RunRecord.files()[0])
	GameSettings.dev_mode = false
	var record_page := await _open_record(path)
	if not record_page.find_children("PlayFrom", "", true, false).is_empty():
		_fail("开发模式关着：没有“从这里开始”")
	GameSettings.dev_mode = true
	record_page = await _open_record(path)
	var rows: Array = record_page._rows.get_children()
	if rows.size() != 4 or rows.any(func(r): return r.find_child("PlayFrom", true, false) == null) \
			or rows.filter(func(r): return r.find_child("PlayOn", true, false) != null) != [rows[-1]]:
		_fail("开发模式开着：每个回合有“从这里开始”，最后一个回合有“接着打”")
		return
	# 从第 2 回合开始：没有正在打的一局，直接进备战页面
	rows[1].find_child("PlayFrom", true, false).pressed.emit()
	await runner._frames(3)
	if AdventureRun.current == null or AdventureRun.current.player.turn != 2 or not manager.current_scene.has_method("apply"):
		_fail("从第 2 回合开始：应进备战页面、第 2 回合")
		return
	# 有正在打的一局：先确认；取消就不动
	record_page = await _open_record(path)
	record_page._rows.get_child(3).find_child("PlayOn", true, false).pressed.emit()
	await runner._frames(1)
	var dialogs := record_page.find_children("*", "Dialog", true, false)
	if dialogs.size() != 1:
		_fail("有正在打的一局时应先确认一次")
		return
	dialogs[0]._close(true)
	await runner._frames(3)
	if AdventureRun.current == null or RunRecord._norm(AdventureRun.current.to_dict()) != stopped:
		_fail("接着打：应回到记录停下的那一刻")
	# 接不了的：暗着、点了说原因
	var data := RunRecord.read(path)
	data.rounds[1].start.player.version = RunState.VERSION - 1
	var old_path := RunRecord.dir.path_join("20000101-0000-abandon.json.gz")
	var file := FileAccess.open(old_path, FileAccess.WRITE)
	file.store_buffer(JSON.stringify(data).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	file.close()
	record_page = await _open_record(old_path)
	var blocked: UiButton = record_page._rows.get_child(1).find_child("PlayFrom", true, false)
	var turn := AdventureRun.current.player.turn
	blocked.pressed.emit()
	await runner._frames(1)
	var notes := record_page.find_children("*", "Dialog", true, false)
	if blocked.modulate.a >= 1.0 or notes.size() != 1 or AdventureRun.current.player.turn != turn:
		_fail("接不了的：按钮暗着，点了说原因、不动正在打的一局")
	for note in notes:
		note.close()
	DirAccess.remove_absolute(old_path)
	# 列表：接出来的这一局放弃之后，有调试的标记（原来那一局用过调试）和"接自"
	RunRecord.abandon()
	AdventureRun.current = null
	RunSave.clear()
	var list := RecordList.new()
	manager._switch(list)
	while list.loading():
		await runner._frames(1)
	await runner._frames(1)
	var first: Node = list._rows.get_child(0)
	var origin: Label = first.find_child("Origin", true, false)
	if origin == null or origin.text != tr("ui.records.from") % [RecordList.file_time(path.get_file()), 4] or first.find_child("DebugMark", true, false) == null:
		_fail("列表：接出来的一局写着“接自 …… 第 4 回合”、有调试的标记，实际 %s" % (origin.text if origin else "没有"))


## 构造出来的记录（tests/builds/supply_mid.json）：列表里写脚本的名字、有调试的标记；一局的页面上最后一个回合有"接着打"
func _check_built() -> void:
	var script: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/builds/supply_mid.json"))
	var path := RunRecord.store_kept(RunBuild.run(script).record.data)
	var list := RecordList.new()
	manager._switch(list)
	while list.loading():
		await runner._frames(1)
	await runner._frames(1)
	var rows: Array = list._rows.get_children().filter(func(r): return r.get_meta("path") == path)
	var origin: Label = rows[0].find_child("Origin", true, false) if rows else null
	if origin == null or origin.text != script.name or rows[0].find_child("DebugMark", true, false) == null:
		_fail("列表：构造出来的一局写脚本的名字、有调试的标记")
	var record_page := await _open_record(path)
	if record_page._rows.get_child(record_page._rows.get_child_count() - 1).find_child("PlayOn", true, false) == null:
		_fail("构造出来的一局停在回合中间：最后一个回合有“接着打”")


func _open_record(path: String) -> RecordPage:
	manager._show_record(path, manager.load_menu_scene)
	await runner._frames(3)
	return manager.current_scene
