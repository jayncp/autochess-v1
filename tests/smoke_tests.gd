extends "res://tests/page_harness.gd"
## 冒烟流程：从主菜单开始（启动时首次打开的对话框、存档坏了用备份恢复、设置），依次是科研模式、闯关、图鉴、冒险模式的商店和一局、
## 主菜单和对局记录、调试工具，最后是手机的安全区。每一段在各自的页面测试里，这里只串流程。由 run_tests.gd 调用，在测试卡移除之后。

const SandboxPageTests := preload("res://tests/sandbox_page_tests.gd")
const LevelPageTests := preload("res://tests/level_page_tests.gd")
const BookPageTests := preload("res://tests/book_page_tests.gd")
const ShopPageTests := preload("res://tests/shop_page_tests.gd")
const AdventurePageTests := preload("res://tests/adventure_page_tests.gd")
const RecordsPageTests := preload("res://tests/records_page_tests.gd")
const DebugPageTests := preload("res://tests/debug_page_tests.gd")
const VersusPageTests := preload("res://tests/versus_page_tests.gd")
const SafeAreaTests := preload("res://tests/safe_area_tests.gd")

## 冒烟流程的各段（TESTS 里的名字），按先后；启动和设置那一段每次都跑（别的段从主菜单接着走）
const PARTS := ["sandbox", "level", "book", "shop", "adventure", "records", "debug", "versus_page", "versus_game", "safe"]


func run_all(parts := PARTS) -> void:
	# 启动时存档坏了：用备份恢复，主菜单弹一次通知，盖在首次打开的对话框（设置文件是新的，没选过"不再弹出"）上面
	TestFiles.write(SaveData.path, "{")
	TestFiles.write(SaveData.path + ".bak", JSON.stringify({"version": 1, "levels": {}}))
	var manager: Node = load("res://scenes/app/scene_manager.tscn").instantiate()
	runner.root.add_child(manager)
	await _frames(2)
	var menu: Node = manager.get_node("MenuScene")
	var notices := menu.find_children("*", "Dialog", true, false)
	if notices.size() != 1:
		failures.append("[smoke-save] 存档用备份恢复时主菜单应弹通知，实际 %d 个" % notices.size())
	var welcomes := menu.find_children("*", "WelcomeDialog", true, false)
	if welcomes.size() != 1 or (notices and Modal.top(runner) != notices[0]):
		failures.append("[smoke-welcome] 启动时应弹首次打开的对话框，读存档的通知盖在它上面，实际 %d 个" % welcomes.size())
	for dialog in notices:
		dialog._close(true)
	if welcomes.size() == 1:
		await _check_welcome(manager, welcomes[0])

	# 设置：改默认速度、紧凑模式、下场时拆开装备，立刻保存
	manager.get_node("MenuScene")._on_settings_pressed()
	await _frames(2)
	var settings: Node = manager.current_scene
	settings.set_speed(0.5)
	GameSettings.load()
	if GameSettings.speed != 0.5 or not settings._speed_buttons[0.5].button_pressed:
		failures.append("[smoke-settings] 改了设置应立刻保存，实际 %s×" % GameSettings.speed)
	var compact: CheckButton = settings.find_child("Compact", true, false)
	if compact == null or compact.button_pressed != GameSettings.compact:
		failures.append("[smoke-settings] 设置里应有紧凑模式的开关，和设置里的值一样")
	else:
		compact.button_pressed = not GameSettings.compact
		GameSettings.load()
		if GameSettings.compact != compact.button_pressed:
			failures.append("[smoke-settings] 切了紧凑模式应立刻保存")
		settings.set_compact(false)
	# 下场时拆开装备：默认开，切了立刻保存
	var split: CheckButton = settings.find_child("SplitEquip", true, false)
	if split == null or not split.button_pressed or not GameSettings.split_equip:
		failures.append("[smoke-settings] 应有下场时拆开装备的开关，默认开")
	else:
		split.button_pressed = false
		GameSettings.load()
		if GameSettings.split_equip:
			failures.append("[smoke-settings] 关掉下场时拆开装备应立刻保存")
		settings.set_split_equip(true)
	# 收起商店后显示：默认是完整对手，点另一块立刻保存
	var views: Dictionary = settings._view_buttons
	if views.keys() != ["full", "foe", "cards"] or not views.full.button_pressed or views.foe.button_pressed or views.cards.button_pressed:
		failures.append("[smoke-settings] 应有收起商店后显示的三个单选块，默认是完整对手")
	else:
		for view in ["foe", "cards", "full"]:
			views[view].pressed.emit()
			GameSettings.load()
			if GameSettings.collapsed_view != view or views.values().filter(func(b): return b.button_pressed) != [views[view]]:
				failures.append("[smoke-settings] 收起商店后显示改成 %s 应立刻保存" % view)
	# 声音：喇叭静音、恢复，拖滑块，改了立刻生效、立刻保存；音效恢复、松开滑块时放一下点击
	for which in ["music", "sfx"]:
		var bus := AudioServer.get_bus_index({"music": "Music", "sfx": "SFX"}[which])
		var speaker: Button = settings._volumes[which].speaker
		var slider: HSlider = settings._volumes[which].slider
		if slider.value != GameSettings.DEFAULT_VOLUMES[which] or AudioServer.is_bus_mute(bus) \
				or not is_equal_approx(AudioServer.get_bus_volume_linear(bus), Audio.volume(slider.value)):
			failures.append("[smoke-settings] %s 的音量应是默认的，实际 %s" % [which, slider.value])
		speaker.pressed.emit()
		GameSettings.load()
		if not AudioServer.is_bus_mute(bus) or slider.editable or GameSettings.sound_on[which]:
			failures.append("[smoke-settings] 点 %s 的喇叭应静音、滑块变灰、立刻保存" % which)
		_listen()
		speaker.pressed.emit()
		_expect_heard(["click"], "点 %s 的喇叭恢复" % which)
		_listen()
		slider.drag_started.emit()
		slider.value = 50
		slider.drag_ended.emit(true)
		_expect_heard(["click"] if which == "sfx" else [], "松开 %s 的滑块" % which)
		GameSettings.load()
		if AudioServer.is_bus_mute(bus) or not is_equal_approx(AudioServer.get_bus_volume_linear(bus), 0.25) or GameSettings.volumes[which] != 50:
			failures.append("[smoke-settings] %s 的滑块拖到 50 应是 −12 dB、立刻保存" % which)
		settings.set_volume(which, GameSettings.DEFAULT_VOLUMES[which])
	# 开发模式：默认关，切了立刻保存
	var dev: CheckButton = settings.find_child("DevMode", true, false)
	if dev == null or dev.button_pressed or GameSettings.dev_mode:
		failures.append("[smoke-settings] 应有开发模式的开关，默认关")
	else:
		dev.button_pressed = true
		GameSettings.load()
		if not GameSettings.dev_mode:
			failures.append("[smoke-settings] 打开开发模式应立刻保存")
		# 新的人机（试玩）：开发模式开着才显示、才算，默认关
		var bots: CheckButton = settings.find_child("NewBots", true, false)
		if bots == null or not bots.is_visible_in_tree() or bots.button_pressed or GameSettings.new_bots_on():
			failures.append("[smoke-settings] 开发模式开着应有新的人机的开关，默认关")
		else:
			bots.button_pressed = true
			GameSettings.load()
			if not GameSettings.new_bots_on():
				failures.append("[smoke-settings] 打开新的人机应立刻保存")
			settings.set_dev_mode(false)
			if bots.is_visible_in_tree() or GameSettings.new_bots_on():
				failures.append("[smoke-settings] 开发模式关着时新的人机不显示、不算")
			bots.button_pressed = false
		settings.set_dev_mode(false)
		GameSettings.load()
		if GameSettings.dev_mode or dev.button_pressed:
			failures.append("[smoke-settings] 关掉开发模式应立刻保存")
	_check_corners(settings, settings.get_node("Head/BackButton"), "[smoke-settings] 设置")
	# 设置里再看首次打开的对话框："不再弹出"记进设置，以后启动不弹
	_listen()
	settings.find_child("Welcome", true, false).pressed.emit()
	if Audio.current != "calm" or Audio.recent.size() != 2 or not "click" in Audio.recent or not "panel_open" in Audio.recent:
		failures.append("[smoke-settings] 点按钮打开面板应放点击和面板打开，音乐是平时的，实际 %s、%s" % [Audio.recent, Audio.current])
	var again: Array = settings.find_children("*", "WelcomeDialog", true, false)
	if again.size() != 1:
		failures.append("[smoke-welcome] 设置里的“查看”应打开首次打开的对话框")
	else:
		again[0].find_child("Never", true, false).pressed.emit()
		await _frames(1)
		GameSettings.load()
		if is_instance_valid(again[0]) or not GameSettings.hide_welcome:
			failures.append("[smoke-welcome] “不再弹出”应关掉对话框、记进设置")
	var version: Button = settings.find_child("Version", true, false)
	if GameVersion.number() == "" or version == null or not version.text.ends_with(" " + GameVersion.number()):
		failures.append("[smoke-settings] 最下面应有一行版本号（项目设置里是 %s）" % GameVersion.number())
	else:
		# 版本号那一行点了打开更新公告
		version.pressed.emit()
		var notes: Array = settings.find_children("*", "UpdateNotesPanel", true, false)
		if notes.size() != 1:
			failures.append("[smoke-settings] 点版本号那一行应打开更新公告")
		for panel in notes:
			panel.free()
	settings._on_back_button_pressed()
	await _frames(2)
	# 从别的页面回主菜单不弹；选过"不再弹出"的，下次启动（主菜单的 greet）也不弹
	menu = manager.get_node("MenuScene")
	var shown := menu.find_children("*", "WelcomeDialog", true, false).size()
	menu.greet()
	shown += menu.find_children("*", "WelcomeDialog", true, false).size()
	if shown != 0:
		failures.append("[smoke-welcome] 回主菜单、选过不再弹出之后启动都不应弹，实际弹了 %d 次" % shown)

	# 科研模式：选卡、拖放规则；设置阵容 → 开始战斗 → 跳过 → 返回 → 主菜单
	# 闯关：展开关卡详情；第一关检查布阵交互规则；两关各布阵一次 → 开始战斗 → 返回；设置里清除闯关记录
	# 图鉴：筛选、排序、点卡放大、快看
	# 冒险模式：备战页面的商店那一半、一局的流程
	# 主菜单、单人模式的选择框、对局记录的页面；调试工具：调试控制台、对局记录里的调试标记
	# 多人：入口、准备房间、备战页、拍卖、战斗、出局、接管
	var tests := {"sandbox": SandboxPageTests, "level": LevelPageTests, "book": BookPageTests, "shop": ShopPageTests,
		"adventure": AdventurePageTests, "records": RecordsPageTests, "debug": DebugPageTests, "versus_page": VersusPageTests}
	for part in parts:
		if tests.has(part):
			await tests[part].new(runner).run_all(manager)
			await _frames(2)
	# 多人的另一半：手机、耗时、连着打两局
	if "versus_game" in parts:
		await VersusPageTests.new(runner).run_games(manager)
		await _frames(2)
	if "safe" in parts:
		await SafeAreaTests.new(runner).run_all()
	manager.free()
	print("冒烟流程：完成")


## 启动时弹的首次打开的对话框：两个按钮、不放叉、点框外关闭；占位的几句整段显示，文字长了框不出屏幕、文字那一块滚动；
## "关闭"只关掉这一次，不动设置（下次启动还弹），Esc 也是
func _check_welcome(manager: Node, welcome: WelcomeDialog) -> void:
	var close: Button = welcome.find_child("Close", true, false)
	if not welcome.close_on_outside or close == null or welcome.find_child("Never", true, false) == null:
		failures.append("[smoke-welcome] 应有“关闭”“不再弹出”两个按钮，点框外关闭")
		return
	var text: RichTextLabel = welcome.find_child("Text", true, false)
	var scroll: ScrollContainer = welcome.find_child("Scroll", true, false)
	var screen := Rect2(Vector2.ZERO, welcome.size).grow(1 - WelcomeDialog.SCREEN_MARGIN)
	if scroll.size.y < text.size.y - 1 or not screen.encloses(welcome._box.get_global_rect()):
		failures.append("[smoke-welcome] 占位的几句应整段显示（%s / %s），框在屏幕里" % [scroll.size.y, text.size.y])
	text.text = "\n".join([text.text, text.text, text.text, text.text])
	welcome._fit()
	await _frames(3)
	if scroll.size.y >= text.size.y or not screen.encloses(welcome._box.get_global_rect()):
		failures.append("[smoke-welcome] 文字长了应滚动（%s / %s），框不出屏幕 %s" % [scroll.size.y, text.size.y, welcome._box.get_global_rect()])
	close.pressed.emit()
	await _frames(1)
	GameSettings.load()
	if is_instance_valid(welcome) or GameSettings.hide_welcome:
		failures.append("[smoke-welcome] “关闭”应只关掉这一次，不记进设置")
	# 下次启动还弹（启动时主菜单调 greet），Esc 关掉也不动设置
	var menu: Node = manager.get_node("MenuScene")
	menu.greet()
	var next: Array = menu.find_children("*", "WelcomeDialog", true, false)
	manager.back()
	await _frames(1)
	GameSettings.load()
	if next.size() != 1 or is_instance_valid(next[0]) or GameSettings.hide_welcome:
		failures.append("[smoke-welcome] 关闭过的下次启动应还弹，Esc 关掉、不记进设置")
