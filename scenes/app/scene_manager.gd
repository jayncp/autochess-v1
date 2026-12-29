extends Node
## 场景切换：主菜单 → 单人模式的选择框（选难度 → 冒险的备战页面、闯关的关卡选择 → 布阵、对局记录）/ 多人的入口（创建、继续房间之后
## 该在哪一页由 VersusFlow 定，它借这里换页面、开战）/ 科研模式 / 图鉴 / 设置。
## 启动时读设置和进度存档，按条件补发皮肤（先通关、后有皮肤的也拿得到），进主菜单时弹首次打开的对话框和读存档的通知（一次启动只一次）。
## Esc 和手机的返回手势也在这里（back）。
## 音乐在这里换：战斗页面放战斗的，别处放平时的（Audio.music 和正在放的一样时不动，所以回放不断）。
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
	Audio.apply_settings()
	SaveData.load()
	SkinDB.grant()
	load_menu_scene()
	get_node("MenuScene").greet()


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


## 回主菜单；solo 为真时打开单人模式的选择框（从闯关、对局记录返回时）
func load_menu_scene(solo := false) -> void:
	Audio.music("calm")
	if has_node("main"):
		get_node("main").queue_free()
	if current_scene:
		current_scene.queue_free()
		current_scene = null
	var menu := MENU.instantiate()
	menu.to_single_mode.connect(_open_solo)
	menu.to_multi_mode.connect(_open_multi)
	menu.to_test_mode.connect(_on_to_test_mode)
	menu.to_book_mode.connect(_on_to_book_mode)
	menu.to_settings.connect(_on_to_settings)
	add_child(menu)
	if solo:
		_open_solo()


## 单人模式的选择框（盖在主菜单上）：冒险（开始、继续、新的一局）、闯关、对局记录
func _open_solo() -> SoloSelect:
	var box := SoloSelect.open(get_node("MenuScene"))
	box.start_run.connect(func(): _start_adventure(box.get_parent()))
	box.continue_run.connect(func():
		AdventureRun.resume()
		_open_adventure())
	box.open_levels.connect(_show_level_select)
	box.open_records.connect(_show_records)
	return box


## 多人的入口（盖在主菜单上）：创建房间、加入房间（连上了才交过来）、继续上次的房间、对局记录
func _open_multi() -> VersusLobby:
	var box := VersusLobby.open(get_node("MenuScene"))
	box.create_room.connect(func(players: int, password: String): start_versus(VersusSession.create(players, password)))
	box.resume_room.connect(func(): start_versus(VersusSession.resume()))
	box.join_room.connect(start_versus)
	box.open_records.connect(_show_versus_records)
	return box


## 多人的对局记录的列表；返回回到主菜单的多人的入口。点一局是它的名次表，返回回到列表
func _show_versus_records() -> void:
	var page := VersusRecordList.new()
	page.back.connect(func():
		load_menu_scene()
		_open_multi())
	page.open_record.connect(func(path: String):
		var result := VersusResult.from_record(path)
		result.back.connect(_show_versus_records)
		_switch(result))
	_switch(page)


## 进多人的房间；离开时（退出、被踢、房间关了）回主菜单，再打开多人的入口，有话要告诉玩家时弹出来
func start_versus(session: VersusSession) -> VersusFlow:
	if session == null:
		return null
	var flow := VersusFlow.open(self, session)
	flow.done.connect(func(note: String):
		flow.queue_free()
		load_menu_scene()
		_open_multi()
		if note:
			Dialog.notice(get_node("MenuScene"), tr("ui.dialog.hint"), note))
	return flow


## 对局记录的列表；返回回到主菜单的单人模式选择框
func _show_records() -> void:
	var page := RecordList.new()
	page.back.connect(load_menu_scene.bind(true))
	page.open_record.connect(func(path: String): _show_record(path, _show_records))
	_switch(page)


## 一局的对局记录；返回回到 back_to（列表，或者结算页）
func _show_record(path: String, back_to: Callable) -> void:
	var page := RecordPage.create(path)
	page.back.connect(back_to)
	page.start_battle.connect(_on_start_battle)
	page.play_from.connect(func(index: int, redo: bool): _play_from(path, index, redo))
	_switch(page)


## 从对局记录的第 index 个回合接着打（开发模式，docs/design/ui.md 6.10）：进备战页面。redo 为真时（"接着打"）
## 回到记录停下的那一刻；重做不下去时停在这个回合的开始，进页面之后提示一句
func _play_from(path: String, index: int, redo: bool) -> void:
	var record := RunRecord.read(path)
	var round: Dictionary = record.rounds[index]
	var redone := redo and RunRecord.redoable(record, round)
	AdventureRun.start_from(record, round, path.get_file(), redone)
	_open_adventure(tr("ui.records.redo_failed") if redo and not redone else "")


## 换成新场景：去掉主菜单或当前场景
func _switch(scene: Node) -> void:
	Audio.music("calm")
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
	select.back_to_menu.connect(load_menu_scene.bind(true))
	_switch(select)


func _on_select_level(level_id: String) -> void:
	var setup := LEVEL_SETUP.instantiate()
	setup.level_id = level_id
	setup.back_to_level_select.connect(_show_level_select)
	setup.next_level.connect(_on_select_level)
	setup.start_battle.connect(_on_start_battle)
	_switch(setup)


## 开新的一局的入口：单人模式的"开始""新的一局"、结算页的"再来一局"都走这里：在 parent 上打开选难度的一层，选了就开始；
## 关掉那一层回到原来的地方（单人模式的选择框、结算页）
func _start_adventure(parent: Node) -> void:
	DifficultySelect.open(parent).chosen.connect(_new_run)


## 开新的一局：存着的那一局删掉（它的对局记录由 AdventureRun.start 记成放弃）
func _new_run(difficulty: String) -> void:
	RunSave.clear()
	AdventureRun.start(randi(), difficulty)
	_open_adventure()


## 备战页面（这一局在 AdventureRun.current）；保存并退出回主菜单。调试的代打之后重新载入（note 不为空时载入之后提示一句）
func _open_adventure(note := "") -> void:
	var page := ADVENTURE.instantiate()
	page.start_battle.connect(_on_start_battle)
	page.reload.connect(_open_adventure)
	page.back_to_menu.connect(func():
		AdventureRun.current = null
		load_menu_scene())
	page.run_over.connect(func():
		var run := AdventureRun.current
		AdventureRun.current = null
		_show_summary(run, SkinDB.grant()))
	_switch(page)
	if note:
		Dialog.notice(page, tr("ui.dialog.hint"), note)


## 一局结束的结算页（出局、止步、通关）：主菜单，或者再来一局（选难度）；new_skins 是这一局结束时按条件新拿到的皮肤（先弹提示，
## 去图鉴看看）。从对局记录返回时不再弹
func _show_summary(run: AdventureRun, new_skins := []) -> void:
	var page := RunSummary.create(run, _record_of(run), new_skins)
	page.to_menu.connect(load_menu_scene)
	page.to_book.connect(_on_to_book_mode)
	page.again.connect(func(): _start_adventure(page))
	page.to_record.connect(func(): _show_record(page.record_path, _show_summary.bind(run)))
	_switch(page)


## 刚打完的这一局的对局记录文件（最近写成的那个，种子对得上）；没有是 ""
func _record_of(run: AdventureRun) -> String:
	var path := RunRecord.last_path
	if path == "" or not FileAccess.file_exists(path):
		return ""
	return path if RunRecord.read(path).header.seed == str(run.config.rng_seed) else ""


## 图鉴；skin 不为空时（结算页、闯关通关的"去图鉴看看"）切到皮肤分区、打开这张皮肤的细看
func _on_to_book_mode(skin := "") -> void:
	var book := BOOK.instantiate()
	book.back_to_menu.connect(load_menu_scene)
	_switch(book)
	if skin:
		book.set_tab("skins")
		book.open_skin(skin)


func _on_to_settings() -> void:
	var settings := SETTINGS.instantiate()
	settings.back_to_menu.connect(load_menu_scene)
	_switch(settings)


## 开战：options 是开战的一方给战斗页面的选项（双方的阵容等，见 battle.gd 的 options）。
## 战斗页面里点了"回放"：重开一个战斗页面（选项由它给），当前场景照样藏着，不知道回放过。
## 结束时弹的获得皮肤的提示（闯关）里点了"去图鉴看看"：关掉战斗，去图鉴看这张皮肤
func _on_start_battle(options: Dictionary) -> void:
	Audio.music("battle")
	var battle := BATTLE.instantiate()
	battle.options = options
	battle.get_node("battle_manager").back_to_last_scene.connect(_on_back_to_last_scene)
	battle.replay.connect(func(again: Dictionary):
		# 换下来的这一页到这一帧结束才删掉，先让出名字
		battle.name = "replayed"
		battle.visible = false
		battle.queue_free()
		_on_start_battle(again))
	battle.to_book.connect(func(skin: String):
		battle.queue_free()
		_on_to_book_mode(skin))
	current_scene.visible = false
	current_scene.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(battle)


func _on_back_to_last_scene() -> void:
	Audio.music("calm")
	get_node("main").queue_free()
	current_scene.visible = true
	current_scene.process_mode = Node.PROCESS_MODE_INHERIT
