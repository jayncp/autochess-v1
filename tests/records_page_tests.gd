extends "res://tests/page_harness.gd"
## 主菜单和对局记录的页面的冒烟检查，由 smoke_tests.gd 的冒烟流程调用：
## 主菜单六项（退出游戏先确认）、右上角的更新公告（红点、面板、切换版本、看过就记进设置）；单人模式的选择框（三种情况：没有、能继续、不能继续；闯关、对局记录的数）；
## 对局记录的列表（新的在上面、几局、点头像是细看而不进这一局、留着是改文件名、删除先确认、点框外不删、删完空着写一句、返回回到选择框）；
## 一局的页面（点列表的一行进去：标题是怎么结束的、回合进度、每个回合一行、点头像是细看、点对手的牌子和"我方"复制阵容码、天赋和事件弹出小牌子和事件卡；看战斗：重算的结果和记录的一样、播完只有返回、回到这一页；
## 战斗规则变了的写一句不能重看战斗、看战斗都灰着；只是数值变了的照样能看，重算的结果和记录的不一样时提示一句、不播；
## 有认不得的卡的那个回合灰着、写一句"灰着的战斗不能重看"；返回回到列表）。
## 记录用机器人打出来（这个进程的临时目录里单独一个子目录），存档也用自己的文件。

var manager: Node


func _init(test_runner) -> void:
	super(test_runner, "[smoke-records] ")


func run_all(manager_: Node) -> void:
	manager = manager_
	_use_records("records/pages")
	RunSave.path = TestFiles.path("pages_run.json")
	RunSave.clear()
	_check_menu()
	await _check_update_notes()
	await _check_solo_states()
	_make_records()
	await _check_record_page()
	await _check_watch_rules()
	await _check_outdated()
	await _check_list()
	RunSave.clear()
	_restore_records()


## 主菜单六项：单人模式、多人模式（灰着）、科研模式、图鉴、设置、退出游戏；退出游戏先确认一次（"退出游戏？"，确定、取消），
## 取消了不退出（确定就真的退出了，不在这里点）
func _check_menu() -> void:
	var menu: Node = manager.get_node("MenuScene")
	var items: Array = menu.get_node("Menu").get_children()
	var names := items.map(func(b): return String(b.name))
	if names != ["single_mode", "multi_mode", "test_mode", "book_mode", "settings", "quit"] or not items[1].disabled:
		_fail("主菜单应是六项（多人模式灰着），实际 %s" % [names])
	items[-1].pressed.emit()
	var dialogs := menu.find_children("*", "Dialog", true, false)
	var texts: Array = dialogs[0].find_children("*", "Button", true, false).map(func(b): return b.text) if dialogs.size() == 1 else []
	if texts != ["ui.dialog.cancel", "ui.dialog.confirm"]:
		_fail("退出游戏应先弹确认框（取消、确定），实际 %s" % [texts])
	for dialog in dialogs:
		dialog._close(false)


## 更新公告：设置里没记过（旧的设置文件）时右上角的按钮带红点；点了打开面板（点框外能关），选最新的一版，
## 右边是它的提醒（有才有）和各组；点目录里的上一版，目录和右边跟着换；Esc 关掉之后红点没了，重新读设置也没有；
## 只看过上一版时又有红点。版本号比较时去掉 -alpha
func _check_update_notes() -> void:
	var menu: Node = manager.get_node("MenuScene")
	var notes := UpdateNotes.entries()
	GameSettings.notes_seen = ""
	GameSettings.save()
	GameSettings.load()
	var button: Button = menu.get_node_or_null("UpdateNotes")
	if button == null or not UpdateNotes.has_unseen():
		_fail("设置里没记过更新公告时，主菜单右上角应有带红点的按钮")
		return
	button.pressed.emit()
	var panels := menu.find_children("*", "UpdateNotesPanel", true, false)
	if panels.size() != 1 or not panels[0].close_on_outside:
		_fail("点右上角的按钮应打开更新公告（点框外能关），实际 %d 个" % panels.size())
		return
	var panel: UpdateNotesPanel = panels[0]
	var shown := func() -> Array:
		var lines: Array = panel.find_child("Content", true, false).find_children("Text", "RichTextLabel", true, false)
		return [panel.selected, panel.find_child("Notice", true, false) != null, panel.find_child("Group0", true, false).text, lines.size()]
	var expected := func(index: int) -> Array:
		var entry: Dictionary = notes[index]
		return [index, entry.has("notice"), tr(UpdateNotes.KIND_KEY + entry.groups[0].type),
			entry.groups.reduce(func(sum, group): return sum + group.items.size(), 0)]
	if shown.call() != expected.call(0):
		_fail("打开时应选最新的一版，右边是它的内容：%s，实际 %s" % [expected.call(0), shown.call()])
	if notes.size() > 1:
		var items: Array = panel.find_child("List", true, false).get_children()
		items[1].pressed.emit()
		if shown.call() != expected.call(1) or not items[1].button_pressed or items[0].button_pressed:
			_fail("点目录里的上一版，目录和右边应跟着换：%s，实际 %s" % [expected.call(1), shown.call()])
	manager.back()
	await _frames(1)
	if is_instance_valid(panel) and not panel.is_queued_for_deletion():
		_fail("Esc 应关掉更新公告")
	if UpdateNotes.has_unseen():
		_fail("看过更新公告之后红点应没了")
	GameSettings.load()
	if UpdateNotes.has_unseen() or GameSettings.notes_seen != notes[0].version:
		_fail("看过的最新一版应记进设置，重新读设置之后也没有红点，实际记的是 %s" % GameSettings.notes_seen)
	if notes.size() > 1:
		GameSettings.notes_seen = notes[1].version
		if not UpdateNotes.has_unseen():
			_fail("只看过上一版时应有红点")
		GameSettings.notes_seen = notes[0].version
	var compares := [UpdateNotes.compare("0.3.1-alpha", "0.3.1"), UpdateNotes.compare("0.10.0", "0.9.2"), UpdateNotes.compare("0.3.0", "0.3.1")]
	if compares != [0, 1, -1]:
		_fail("版本号比较应去掉 -alpha、一段一段比数，实际 %s" % [compares])


## 点对手的强弱的牌子（那一列）、"我方"那块牌子：复制这一方的阵容码（显示的阵容：开战过的按最后一次开战，只有角色和装备），
## 上面飘一句"已复制阵容码"；拖动（移动超过点一下的距离）不复制；有认不得的卡时抖一下、不复制
func _check_copy(page: RecordPage, record: Dictionary) -> void:
	var index: int = range(record.rounds.size()).filter(func(i): return not record.rounds[i].battles.is_empty())[0]
	var round: Dictionary = record.rounds[index]
	var row: Node = page._rows.get_child(index)
	var tier: Control = row.find_child("Foe", true, false).get_child(0)
	var ally: Control = row.find_child("Ally", true, false)
	_tap(tier)
	var enemy := LineupCode.write(RunRecord.lineup_of(round.battles[-1].enemy))
	if page.copied != enemy or page.get_node_or_null("Copied") == null:
		_fail("点对手的牌子应复制对手的阵容码 %s、飘一句“已复制阵容码”，实际 %s" % [enemy, page.copied])
	_tap(ally)
	var mine := LineupCode.write(RunRecord.lineup_of(round.lineup))
	if page.copied != mine or page.get_node("Copied").get_child(0).text != tr("ui.records.copied"):
		_fail("点“我方”应复制我方的阵容码 %s，实际 %s" % [mine, page.copied])
	page.copied = ""
	tier.gui_input.emit(_left(true, tier.get_global_rect().get_center()))
	tier.gui_input.emit(_left(false, tier.get_global_rect().get_center() + Vector2(0, 40)))
	if page.copied != "":
		_fail("在牌子上拖动（滚动）不应复制")
	if page.copy_lineup(ally, [["ghost", ""]]) != "" or page.copied != "" or not ally.has_meta("shake"):
		_fail("有认不得的卡时应抖一下、不复制")


## 选择框的三种情况（冒险那一块的内容和按钮），闯关、对局记录的数
func _check_solo_states() -> void:
	var box: SoloSelect = _solo_box(manager)
	var buttons := func(b: SoloSelect) -> Array:
		return ["Start", "Continue", "NewRun"].filter(func(n): return b.find_child(n, true, false) != null)
	if buttons.call(box) != ["Start"]:
		_fail("没有存着的一局：只有“开始”，实际 %s" % [buttons.call(box)])
	var ids := LevelDB.all().keys()
	var cleared := ids.filter(func(id): return SaveData.is_cleared(id)).size()
	var values := box.find_children("Value", "Label", true, false).map(func(l): return l.text)
	if values != [tr("ui.solo.cleared") % [cleared, ids.size()], tr("ui.solo.records") % RunRecord.files().size()]:
		_fail("闯关、对局记录的数不对：%s" % [values])
	box.close()
	# 能继续：开一局存着（不进页面）
	var run := AdventureRun.new(RunConfig.for_adventure(31))
	run.persist = true
	run.begin()
	box = _solo_box(manager)
	if buttons.call(box) != ["Continue", "NewRun"] or box.find_child("Talents", true, false) == null:
		_fail("能继续：继续、新的一局和这一局的样子，实际 %s" % [buttons.call(box)])
	# 新的一局要确认：点框外是取消，这一局还在
	box.find_child("NewRun", true, false).pressed.emit()
	await _frames(1)
	var dialogs := box.find_children("*", "Dialog", true, false)
	if dialogs.size() != 1:
		_fail("能继续时点“新的一局”应先确认一次")
	for dialog in dialogs:
		dialog.close()
	await _frames(1)
	if RunSave.check() != "" or manager.current_scene != null:
		_fail("取消之后这一局还在、还在主菜单")
	box.close()
	# 不能继续（来自旧版本）：一行红字和"新的一局"，不确认
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RunSave.path))
	saved.run.player.version = RunState.VERSION - 1
	FileAccess.open(RunSave.path, FileAccess.WRITE).store_string(JSON.stringify(saved))
	box = _solo_box(manager)
	var note: Array = box.find_children("Note", "Label", true, false).map(func(l): return l.text)
	if buttons.call(box) != ["NewRun"] or note != [tr("ui.adventure.cannot_old")]:
		_fail("不能继续：只有“新的一局”和说明，实际 %s %s" % [buttons.call(box), note])
	box.close()
	RunSave.clear()
	await _frames(1)


## 机器人打三局（出局两局，一局第 4 回合放弃），记录写进这一组测试的目录
func _make_records() -> void:
	for name in RunRecord.files():
		DirAccess.remove_absolute(RunRecord.dir.path_join(name))
	for seed_value in [41, 42, 43]:
		var run := AdventureRun.start(seed_value, "easy", true)
		var bot := RunBot.new(run.player)
		while run.end == "" and not (seed_value == 43 and run.player.turn == 4):
			bot.play_round(run)
	AdventureRun.start(44, "easy", true)
	AdventureRun.current = null
	RunSave.clear()


## 一局的页面：从列表点一行进；标题、回合进度、每个回合一行；旧版本的写一句；返回回到列表
func _check_record_page() -> void:
	# 一局改成旧版本（战斗规则的版本不一样），放在最早
	var old_path := RunRecord.dir.path_join("20000101-0000-out.json.gz")
	var old := RunRecord.read(RunRecord.dir.path_join(RunRecord.files()[-1]))
	old.header.battle_version = BattleSim.VERSION - 1
	JsonIO.write(old_path, JSON.stringify(old).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	_click_tile(_solo_box(manager).find_child("Records", true, false))
	await _frames(2)
	var list = manager.current_scene
	while list.loading():
		await _frames(1)
	var rows: Array = list._rows.get_children()
	var path: String = rows[1].get_meta("path")
	rows[1].pressed.emit()
	await _frames(2)
	var page = manager.current_scene
	var record := RunRecord.read(path)
	if not page is RecordPage or page.path != path:
		_fail("点列表的一行应进这一局的页面")
		return
	var info := RunRecord.overview(record)
	if page.find_child("Title", true, false).text != "ui.adventure.out":
		_fail("标题应是怎么结束的（出局）")
	var track: RoundTrack = page.find_child("Track", true, false)
	if track.results != info.results or track.rounds != 20 or track.current != 0:
		_fail("回合进度应是每个回合的结果、20 个回合、没有这一回合")
	var round_rows: Array = page._rows.get_children()
	if round_rows.map(func(r): return String(r.name)) != record.rounds.map(func(r): return "Round%d" % r.turn):
		_fail("每个回合一行：%s" % [round_rows.map(func(r): return r.name)])
	if page.find_child("OldNote", true, false) != null:
		_fail("版本一样的记录不写“来自旧版本”")
	# 简单难度的对手全部看得到：强弱的牌子下面没有看法的图标
	if round_rows.any(func(r): return r.find_child("View", true, false) != null):
		_fail("全部看得到的对手不画看法的图标")
	var tier: VBoxContainer = page._tier({"tier": "strong", "view": "order"})
	var view: TextureRect = tier.find_child("View", false, false)
	if view == null or view.texture != FoeRow.VIEW_ICONS.order or view.tooltip_text != tr("ui.difficulty.view_order"):
		_fail("当时看不全的对手：牌子下面是那时的看法的图标，悬停写是哪一种")
	tier.free()
	# 头像：点一下是这个单位（角色带着装备、带着当时的加成）的细看；没有快看（悬停不接）
	var units: Array = _units_in(round_rows[0])
	if units.is_empty() or not units.all(func(u): return u.mouse_filter == Control.MOUSE_FILTER_PASS and u.mouse_entered.get_connections().is_empty()):
		_fail("一局的页面：每个回合一行里的头像能点（PASS，滚动照常），悬停没有快看")
	else:
		var detail: CardDetail = _tap_unit(units[-1], page)
		if not _unit_detail_ok(detail, units[-1].get_meta("unit")):
			_fail("一局的页面：点头像应打开这个单位的细看 %s" % [units[-1].get_meta("unit")])
		if detail:
			detail.free()
	_check_copy(page, record)
	await _check_popups(page, record)
	# 觉醒牌的头像盖着流金蒙版（和卡面同一个着色器），原版的没有
	var gilded := func(id: String) -> bool:
		var portrait := UnitPortrait.small(id, "", 40)
		var found := portrait.find_children("*", "ColorRect", true, false).any(func(c): return c.material is ShaderMaterial and c.material.shader == CardFace.GILD_SHADER)
		portrait.free()
		return found
	if not gilded.call("tiger_awakened") or gilded.call("tiger"):
		_fail("觉醒牌的小头像应盖着流金蒙版，原版的没有")
	await _check_watch(page, record)
	page.find_child("Back", true, false).pressed.emit()
	await _frames(2)
	list = manager.current_scene
	if not list is RecordList:
		_fail("一局的页面的返回应回到列表")
		return
	while list.loading():
		await _frames(1)
	list._rows.get_children()[-1].pressed.emit()
	await _frames(2)
	page = manager.current_scene
	var old_note: Label = page.find_child("OldNote", true, false) if page is RecordPage else null
	if not page is RecordPage or page.path != old_path or old_note == null or old_note.text != tr("ui.records.old"):
		_fail("战斗规则变了的记录：概况里写一句“来自旧版本，不能重看战斗”")
	elif page.find_children("Watch", "Button", true, false).any(func(b): return not b.disabled):
		_fail("旧版本的记录：看战斗都灰着")
	DirAccess.remove_absolute(old_path)
	manager.load_menu_scene()
	await _frames(2)


## 一局的页面每一行里的天赋、事件：PC 悬停弹出天赋的小牌子（徽章和说明）、事件卡（这个事件），移开关掉；
## 手机点一下弹出、再点一下关掉，点别处关掉、滚动关掉
func _check_popups(page: RecordPage, record: Dictionary) -> void:
	var talent_row: Variant = record.rounds.filter(func(r): return r.talents).front()
	var event_row: Variant = record.rounds.filter(func(r): return r.get("event", {}).get("event", "") != "").front()
	if talent_row == null or event_row == null:
		_fail("一局的页面：这一局应有拿到天赋、选了事件的回合")
		return
	var badge: Control = page.find_child("Round%d" % talent_row.turn, true, false).find_child("Talents", true, false).get_child(0)
	var icon: Control = page.find_child("Round%d" % event_row.turn, true, false).find_child("Event", true, false)
	badge.mouse_entered.emit()
	var tip: Control = page.find_child("TalentTip", true, false)
	if tip == null or not tip.find_children("*", "Label", true, false).any(func(l): return l.text == TalentDB.desc(talent_row.talents[0])):
		_fail("一局的页面：PC 悬停天赋应弹出它的小牌子（徽章和说明）")
	badge.mouse_exited.emit()
	if page._popup != null:
		_fail("一局的页面：移开天赋应关掉小牌子")
	icon.mouse_entered.emit()
	var card: EventCard = page.find_child("EventPopup", true, false)
	if card == null or card.event != event_row.event.event or card.size.y < 300:
		_fail("一局的页面：PC 悬停事件应弹出它的事件卡")
	icon.mouse_exited.emit()
	global_var.touch = true
	_tap(badge)
	var opened: bool = page._popup is PanelContainer and page._popup_source == badge
	_tap(badge)
	if not opened or page._popup != null:
		_fail("一局的页面：手机上点一下天赋弹出小牌子、再点一下关掉")
	_tap(icon)
	opened = page._popup is EventCard
	page._input(_left(true, Vector2(5, page.size.y - 5)))
	if not opened or page._popup != null:
		_fail("一局的页面：手机上点一下事件弹出事件卡、点别处关掉")
	_tap(icon)
	page._scroll.get_v_scroll_bar().value_changed.emit(10.0)
	if page._popup != null:
		_fail("一局的页面：滚动时关掉弹出的")
	global_var.touch = false
	await _frames(1)


## 看战斗放宽的规则（RunRecord.watchable）：数据的指纹变了照样能看；重算的结果和记录的不一样时提示、不播；
## 有认不得的卡的那个回合灰着
func _check_watch_rules() -> void:
	var source := RunRecord.read(RunRecord.dir.path_join(RunRecord.files()[-1]))
	var fought: Array = source.rounds.filter(func(r): return not r.battles.is_empty())
	var changed := source.duplicate(true)
	for round in changed.rounds:
		round.fingerprint = "0000"
	var tampered: Dictionary = changed.rounds.filter(func(r): return not r.battles.is_empty())[0]
	tampered.battles[-1].fortune += 1
	var path := RunRecord.dir.path_join("20000102-0000-out.json.gz")
	JsonIO.write(path, JSON.stringify(changed).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	manager._show_record(path, manager.load_menu_scene)
	await _frames(2)
	var page: RecordPage = manager.current_scene
	var buttons: Array = page.find_children("Watch", "Button", true, false)
	if page.find_child("OldNote", true, false) != null or buttons.filter(func(b): return not b.disabled).size() != fought.size():
		_fail("只是数据变了：不写“来自旧版本”，开战过的回合都能看")
	page.find_child("Round%d" % tampered.turn, true, false).find_child("Watch", true, false).pressed.emit()
	await _frames(2)
	var notices: Array = page.find_children("*", "Dialog", true, false)
	if manager.has_node("main") or notices.size() != 1:
		_fail("重算的结果和记录的不一样：提示一句、不播")
	for notice in notices:
		notice.close()
	await _frames(1)
	var other: Dictionary = fought[-1] if fought.size() > 1 else fought[0]
	if other.turn != tampered.turn:
		page.find_child("Round%d" % other.turn, true, false).find_child("Watch", true, false).pressed.emit()
		await _frames(2)
		if not manager.has_node("main"):
			_fail("只是数据变了、重算的结果一样的：照样播")
		else:
			manager._on_back_to_last_scene()
			await _frames(2)
	# 有认不得的卡：那个回合灰着，别的照样能看，写一句"灰着的战斗不能重看"
	var unknown := source.duplicate(true)
	var ghost: Dictionary = unknown.rounds.filter(func(r): return not r.battles.is_empty())[0]
	ghost.battles[-1].mine[0].card = "ghost"
	JsonIO.write(path, JSON.stringify(unknown).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	manager._show_record(path, manager.load_menu_scene)
	await _frames(2)
	page = manager.current_scene
	var note: Label = page.find_child("OldNote", true, false)
	var disabled: Array = page.find_children("Watch", "Button", true, false).filter(func(b): return b.disabled)
	var ghost_button: Button = page.find_child("Round%d" % ghost.turn, true, false).find_child("Watch", true, false)
	var unfought: int = source.rounds.size() - fought.size()
	if note == null or note.text != tr("ui.records.old_some") or not ghost_button.disabled or disabled.size() != unfought + 1:
		_fail("有认不得的卡：那个回合灰着、别的能看，写一句“灰着的战斗不能重看”")
	DirAccess.remove_absolute(path)
	manager.load_menu_scene()
	await _frames(2)


## 看战斗：最后一个开战过的回合，播的是记录里最后一次开战（重算的胜负和记录的一样），播完只有"返回"、能回放，回到这一页
func _check_watch(page: RecordPage, record: Dictionary) -> void:
	var fought: Array = record.rounds.filter(func(r): return not r.battles.is_empty())
	var round: Dictionary = fought[-1]
	var row: Node = page.find_child("Round%d" % round.turn, true, false)
	var button: Button = row.find_child("Watch", true, false)
	if button.disabled:
		_fail("开战过的回合，看战斗能点")
		return
	button.pressed.emit()
	await _frames(3)
	if not manager.has_node("main") or page.visible:
		_fail("看战斗应盖上战斗页面")
		return
	var battle_manager: Node = manager.get_node("main/battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	battle_manager._on_skip_button_pressed()
	while battle_manager.winner == 0:
		await _frames(1)
	if AdventureRun.RESULTS[battle_manager.winner] != round.battles[-1].result:
		_fail("看战斗重算的结果应和记录的一样：%s，记录是 %s" % [AdventureRun.RESULTS[battle_manager.winner], round.battles[-1].result])
	var ui: Node = manager.get_node("main")
	if not ui.find_child("BackButton", true, false).visible or ui._buttons.visible:
		_fail("看战斗播完只有“返回”")
	await _replay_twice(manager, "看战斗")
	manager.get_node("main").find_child("BackButton", true, false).pressed.emit()
	await _frames(3)
	if manager.has_node("main") or manager.current_scene != page or not page.visible:
		_fail("看战斗的返回应回到这一局的页面")


## 别的格式的记录（来自旧版本，只读当前格式的）：读不出来、认得出格式；列表里只写一行时间和"来自旧版本"，不能点开、没有书签，能删
func _check_outdated() -> void:
	var path := RunRecord.dir.path_join("20000103-0000-out.json.gz")
	var old := RunRecord.read(RunRecord.dir.path_join(RunRecord.files()[-1]))
	old.header.format = RunRecord.FORMAT - 1
	JsonIO.write(path, JSON.stringify(old).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	if not RunRecord.read(path).is_empty() or RunRecord.format_of(path) != RunRecord.FORMAT - 1:
		_fail("别的格式的记录：读不出来，认得出是哪个格式")
	_click_tile(_solo_box(manager).find_child("Records", true, false))
	await _frames(2)
	var list = manager.current_scene
	while list.loading():
		await _frames(1)
	var rows: Array = list._rows.get_children().filter(func(r): return r.get_meta("path") == path)
	if rows.size() != 1:
		_fail("别的格式的记录在列表里有一行")
	else:
		var row: TilePanel = rows[0]
		var texts: Array = row.find_children("*", "Label", true, false).map(func(l): return l.text)
		if texts != [RecordList.file_time(path.get_file()), tr("ui.records.outdated")] or row.clickable \
				or row.find_child("Keep", true, false) != null or row.find_child("Delete", true, false) == null:
			_fail("别的格式的记录：只写时间和“来自旧版本”，不能点开、没有书签，能删：%s" % [texts])
		row.find_child("Delete", true, false).pressed.emit()
		await _frames(1)
		list.find_children("*", "Dialog", true, false)[0]._close(true)
		await _frames(2)
		if FileAccess.file_exists(path):
			_fail("别的格式的记录：确认删除之后文件没了")
	DirAccess.remove_absolute(path)
	manager.load_menu_scene()
	await _frames(2)


## 列表：从选择框进；几局、每一行；留着、删除；返回回到选择框
func _check_list() -> void:
	var files := RunRecord.files()
	_click_tile(_solo_box(manager).find_child("Records", true, false))
	await _frames(2)
	var page = manager.current_scene
	if not page is RecordList:
		_fail("点对局记录应进对局记录的列表")
		return
	while page.loading():
		await _frames(1)
	var rows: Array = page._rows.get_children()
	if rows.map(func(r): return r.get_meta("path").get_file()) != files or files.size() != 3:
		_fail("列表应是打完的每一局、新的在上面：%s" % [rows.map(func(r): return r.get_meta("path").get_file())])
		return
	if page.find_child("Count", true, false).text != tr("ui.solo.records") % 3:
		_fail("标题旁边应写几局")
	var results: Array = rows.map(func(r): return r.find_child("Result", true, false).text)
	if results[0] != tr("ui.records.abandon") or results.slice(1).any(func(t): return t != tr("ui.adventure.out")):
		_fail("怎么结束的：放弃的写未完成、出局的写出局，实际 %s" % [results])
	# 头像：点一下是这张牌的细看，这一行不跟着进这一局（盖着细看面板时松开不算点这一行）
	var portrait: Control = _units_in(rows[1])[0]
	var opened := []
	rows[1].pressed.connect(func(): opened.append(true))
	var detail: CardDetail = _tap_unit(portrait, page)
	for pressed in [true, false]:
		rows[1]._gui_input(_left(pressed, portrait.get_global_rect().get_center()))
	if not _unit_detail_ok(detail, portrait.get_meta("unit")) or opened or manager.current_scene != page:
		_fail("列表里点头像应打开这张牌的细看，不进这一局")
	if detail:
		detail.free()
	# 留着：点书签改文件名（-keep），再点改回来
	var row: TilePanel = rows[1]
	var path: String = row.get_meta("path")
	row.find_child("Keep", true, false).pressed.emit()
	if not RunRecord.kept(row.get_meta("path")) or FileAccess.file_exists(path) or not FileAccess.file_exists(row.get_meta("path")):
		_fail("点书签应标记留着（改文件名）")
	row.find_child("Keep", true, false).pressed.emit()
	if row.get_meta("path") != path or not FileAccess.file_exists(path):
		_fail("再点一下取消留着（改回来）")
	# 删除：先确认，点框外不删；确认了删掉文件和这一行
	row.find_child("Delete", true, false).pressed.emit()
	await _frames(1)
	var dialogs: Array = page.find_children("*", "Dialog", true, false)
	if dialogs.size() != 1:
		_fail("删除应先确认一次")
		return
	dialogs[0].close()
	await _frames(1)
	if not FileAccess.file_exists(path) or page._rows.get_child_count() != 3:
		_fail("取消删除：文件和这一行都还在")
	row.find_child("Delete", true, false).pressed.emit()
	await _frames(1)
	page.find_children("*", "Dialog", true, false)[0]._close(true)
	await _frames(2)
	if FileAccess.file_exists(path) or page._rows.get_child_count() != 2 or page.find_child("Count", true, false).text != tr("ui.solo.records") % 2:
		_fail("确认删除：文件、这一行都没了，几局跟着变")
	if page.find_child("Empty", true, false).visible:
		_fail("还有记录时不写“还没有对局记录”")
	# 返回：主菜单，单人模式的选择框开着
	page.find_child("Back", true, false).pressed.emit()
	await _frames(2)
	var boxes := manager.find_children("*", "SoloSelect", true, false)
	if manager.current_scene != null or boxes.size() != 1:
		_fail("列表的返回应回到主菜单、单人模式的选择框开着")
	for box in boxes:
		box.close()
	await _frames(1)
