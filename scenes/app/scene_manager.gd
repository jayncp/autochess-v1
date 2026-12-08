extends Node
## 场景切换：主菜单 → 科研模式 / 闯关（关卡选择 → 布阵）/ 冒险（备战页面）/ 图鉴 / 设置。启动时读设置和进度存档。
## Esc 和手机的返回手势也在这里（back）。
## 开战时战斗场景盖在当前场景上面，当前场景隐藏并停用（停用后它的卡牌不参与物理拾取），战斗结束后回到它。

const MENU := preload("res://scenes/menu/menu.tscn")
const SANDBOX := preload("res://scenes/sandbox/sandbox.tscn")
const LEVEL_SELECT := preload("res://scenes/level/level_select.tscn")
const LEVEL_SETUP := preload("res://scenes/level/level_setup.tscn")
const BOOK := preload("res://scenes/book/book.tscn")
const ADVENTURE := preload("res://scenes/adventure/build.tscn")
const SETTINGS := preload("res://scenes/settings/settings.tscn")
const BATTLE := preload("res://scenes/battle/battle.tscn")

## 当前的场景（主菜单以外）；在主菜单时为 null
var current_scene = null


func _ready() -> void:
	GameSettings.load()
	SaveData.load()
	load_menu_scene()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		back(true)


## Esc / 手机的返回手势：正在拖卡就先取消拖动；有盖着的一层（面板、菜单、设置、对话框）就关掉最上面的；
## 没有就打开当前页面的菜单；设置页面回主菜单；在主菜单上，返回手势退出游戏（和系统默认的一样）
func back(gesture := false) -> void:
	for drag in get_tree().get_nodes_in_group(BoardDrag.GROUP):
		if drag.cancel_drag():
			return
	var top := Modal.top(get_tree())
	if top:
		top.close()
		return
	var page: Node = get_node("main") if has_node("main") else current_scene
	if page and page.has_method("open_menu"):
		page.open_menu()
	elif page is SettingsScene:
		page.back_to_menu.emit()
	elif page == null and gesture:
		get_tree().quit()


func load_menu_scene() -> void:
	if has_node("main"):
		get_node("main").queue_free()
	if current_scene:
		current_scene.queue_free()
		current_scene = null
	var menu := MENU.instantiate()
	menu.to_test_mode.connect(_on_to_test_mode)
	menu.to_single_mode.connect(_show_level_select)
	menu.to_adventure.connect(_on_to_adventure)
	menu.to_book_mode.connect(_on_to_book_mode)
	menu.to_settings.connect(_on_to_settings)
	add_child(menu)


## 换成新场景：去掉主菜单或当前场景
func _switch(scene: Node) -> void:
	if has_node("MenuScene"):
		get_node("MenuScene").queue_free()
	if current_scene:
		current_scene.queue_free()
	current_scene = scene
	add_child(scene)


func _on_to_test_mode() -> void:
	var sandbox := SANDBOX.instantiate()
	sandbox.start_battle.connect(_on_start_battle)
	sandbox.back_to_menu.connect(load_menu_scene)
	_switch(sandbox)


func _show_level_select() -> void:
	var select := LEVEL_SELECT.instantiate()
	select.select_level.connect(_on_select_level)
	select.back_to_menu.connect(load_menu_scene)
	_switch(select)


func _on_select_level(level_id: String) -> void:
	var setup := LEVEL_SETUP.instantiate()
	setup.level_id = level_id
	setup.back_to_level_select.connect(_show_level_select)
	setup.start_battle.connect(_on_start_battle)
	_switch(setup)


## 冒险：没有存着的一局就直接开始；有就弹入口的对话框（继续、新的一局；不能继续时只有新的一局）
func _on_to_adventure() -> void:
	if RunSave.check() == "none":
		_new_run()
		return
	var entry := AdventureEntry.open(get_node("MenuScene"))
	entry.continued.connect(func():
		AdventureRun.current = RunSave.load_run()
		_open_adventure())
	entry.started.connect(_new_run)


## 新的一局（这一版直接开始，以后先选难度）：存着的那一局删掉
func _new_run() -> void:
	RunSave.clear()
	AdventureRun.start()
	_open_adventure()


## 备战页面（这一局在 AdventureRun.current）；保存并退出回主菜单
func _open_adventure() -> void:
	var page := ADVENTURE.instantiate()
	page.start_battle.connect(_on_start_battle)
	page.back_to_menu.connect(func():
		AdventureRun.current = null
		load_menu_scene())
	page.run_over.connect(func():
		var run := AdventureRun.current
		AdventureRun.current = null
		_show_summary(run))
	_switch(page)


## 一局结束的结算页（出局、止步、通关）：主菜单，或者再来一局（这一版直接开始，以后进选难度）
func _show_summary(run: AdventureRun) -> void:
	var page := RunSummary.create(run)
	page.to_menu.connect(load_menu_scene)
	page.again.connect(_new_run)
	_switch(page)


func _on_to_book_mode() -> void:
	var book := BOOK.instantiate()
	book.back_to_menu.connect(load_menu_scene)
	_switch(book)


func _on_to_settings() -> void:
	var settings := SETTINGS.instantiate()
	settings.back_to_menu.connect(load_menu_scene)
	_switch(settings)


## 开战：options 是开战的一方给战斗页面的选项（见 battle.gd 的 options），闯关、科研模式不给
func _on_start_battle(options := {}) -> void:
	var battle := BATTLE.instantiate()
	battle.options = options
	battle.get_node("battle_manager").back_to_last_scene.connect(_on_back_to_last_scene)
	current_scene.visible = false
	current_scene.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(battle)


func _on_back_to_last_scene() -> void:
	get_node("main").queue_free()
	current_scene.visible = true
	current_scene.process_mode = Node.PROCESS_MODE_INHERIT
