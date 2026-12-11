extends "res://tests/page_harness.gd"
## 冒烟流程：从主菜单开始（启动时存档坏了用备份恢复、设置），依次是科研模式、闯关、图鉴、冒险模式的商店和一局、
## 主菜单和对局记录、调试工具，最后是手机的安全区。每一段在各自的页面测试里，这里只串流程。由 run_tests.gd 调用，在测试卡移除之后。

const SandboxPageTests := preload("res://tests/sandbox_page_tests.gd")
const LevelPageTests := preload("res://tests/level_page_tests.gd")
const BookPageTests := preload("res://tests/book_page_tests.gd")
const ShopPageTests := preload("res://tests/shop_page_tests.gd")
const AdventurePageTests := preload("res://tests/adventure_page_tests.gd")
const RecordsPageTests := preload("res://tests/records_page_tests.gd")
const DebugPageTests := preload("res://tests/debug_page_tests.gd")
const SafeAreaTests := preload("res://tests/safe_area_tests.gd")


func run_all() -> void:
	# 启动时存档坏了：用备份恢复，主菜单弹一次通知
	TestFiles.write(SaveData.path, "{")
	TestFiles.write(SaveData.path + ".bak", JSON.stringify({"version": 1, "levels": {}}))
	var manager: Node = load("res://scenes/app/scene_manager.tscn").instantiate()
	runner.root.add_child(manager)
	await _frames(2)
	var notices := manager.get_node("MenuScene").find_children("*", "Dialog", true, false)
	if notices.size() != 1:
		failures.append("[smoke-save] 存档用备份恢复时主菜单应弹通知，实际 %d 个" % notices.size())
	for dialog in notices:
		dialog._close(true)

	# 设置：改默认速度，立刻保存；紧凑模式不在设置里（在齿轮菜单里）
	manager.get_node("MenuScene")._on_settings_pressed()
	await _frames(2)
	var settings: Node = manager.current_scene
	settings.set_speed(0.5)
	GameSettings.load()
	if GameSettings.speed != 0.5 or not settings._speed_buttons[0.5].button_pressed:
		failures.append("[smoke-settings] 改了设置应立刻保存，实际 %s×" % GameSettings.speed)
	if settings.has_method("set_compact"):
		failures.append("[smoke-settings] 紧凑模式应只在齿轮菜单里")
	# 开发模式：默认关，切了立刻保存
	var dev: CheckButton = settings.find_child("DevMode", true, false)
	if dev == null or dev.button_pressed or GameSettings.dev_mode:
		failures.append("[smoke-settings] 应有开发模式的开关，默认关")
	else:
		dev.button_pressed = true
		GameSettings.load()
		if not GameSettings.dev_mode:
			failures.append("[smoke-settings] 打开开发模式应立刻保存")
		settings.set_dev_mode(false)
		GameSettings.load()
		if GameSettings.dev_mode or dev.button_pressed:
			failures.append("[smoke-settings] 关掉开发模式应立刻保存")
	_check_corners(settings, settings.get_node("Head/BackButton"), "[smoke-settings] 设置")
	var version: Label = settings.find_child("Version", true, false)
	if GameVersion.number() == "" or version == null or not version.text.ends_with(" " + GameVersion.number()):
		failures.append("[smoke-settings] 最下面应有一行版本号（项目设置里是 %s）" % GameVersion.number())
	settings._on_back_button_pressed()
	await _frames(2)

	# 科研模式：选卡、拖放规则；设置阵容 → 开始战斗 → 跳过 → 返回 → 主菜单
	await SandboxPageTests.new(runner).run_all(manager)
	# 闯关：展开关卡详情；第一关检查布阵交互规则；两关各布阵一次 → 开始战斗 → 返回；设置里清除闯关记录
	await LevelPageTests.new(runner).run_all(manager)
	# 图鉴：筛选、排序、点卡放大、快看
	await BookPageTests.new(runner).run_all(manager)

	# 冒险模式：备战页面的商店那一半、一局的流程
	await ShopPageTests.new(runner).run_all(manager)
	await _frames(2)
	await AdventurePageTests.new(runner).run_all(manager)
	await _frames(2)
	# 主菜单、单人模式的选择框、对局记录的页面
	await RecordsPageTests.new(runner).run_all(manager)
	await _frames(2)
	# 调试工具：调试控制台、对局记录里的调试标记
	await DebugPageTests.new(runner).run_all(manager)
	await _frames(2)

	await SafeAreaTests.new(runner).run_all()
	manager.free()
	print("冒烟流程：完成")
